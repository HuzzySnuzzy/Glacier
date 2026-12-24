-- So many routes at once, and a slot that always comes back.
--   lua5.1 tools/test_routeslots.lua [repo root]

local ROOT = arg and arg[1] or "."
local Slots = dofile(ROOT .. "/src/ReplicatedStorage/GlacierModules/RouteSlots.luau")

local failed, count = 0, 0
local function check(ok, what)
	count = count + 1
	if not ok then
		failed = failed + 1
		print("FAIL: " .. what)
	end
end

local later = {}
local function delay(seconds, fn) table.insert(later, { seconds, fn }) end
local function pass()
	local due = later
	later = {}
	for _, each in ipairs(due) do each[2]() end
end

-- One that works.
local s, who = Slots.New(2, delay), {}
local ok, got = s:Run(who, "computing", function()
	check(who.computing and s.busy == 1 and s:Free(), "taken while it is worked out")
	return "path"
end)
check(ok and got == "path" and s.busy == 0 and who.computing == nil, "and back after")
check(later[1][1] == Slots.LATE, "watched for " .. Slots.LATE .. " seconds")
pass()
check(s.busy == 0, "once: the watch gives back nothing more")

-- One that goes wrong, a hundred times over.
for _ = 1, 100 do
	ok, got = s:Run(who, "computing", function() error("no such part") end)
	check(not ok and string.find(tostring(got), "no such part") ~= nil, "it says what")
end
pass()
check(s.busy == 0 and s:Free() and who.computing == nil, "a hundred that went wrong took none away: " .. s.busy)

-- Ones that never answer: every slot taken, and then not.
local stuck = {}
for i = 1, 2 do
	stuck[i] = { who = {} }
	stuck[i].co = coroutine.create(function() return s:Run(stuck[i].who, "computing", function() return coroutine.yield() end) end)
end
-- (Lua 5.1 cannot wait inside a pcall; Roblox can. Its own, that can, here.)
local real = pcall
pcall = function(fn, ...) return true, fn(...) end
for i = 1, 2 do coroutine.resume(stuck[i].co) end
check(s.busy == 2 and not s:Free(), "both out")
check(stuck[1].who.computing ~= nil, "and it knows it is waiting")
pass()
check(s.busy == 0 and s:Free(), "both back, late")
check(stuck[1].who.computing == nil, "and it may ask again")

-- One of them asks again, and THEN the first answers.
local again = coroutine.create(function() return s:Run(stuck[1].who, "computing", function() return coroutine.yield() end) end)
coroutine.resume(again)
local mine = stuck[1].who.computing
coroutine.resume(stuck[1].co, "late")
check(s.busy == 1 and stuck[1].who.computing == mine and mine ~= nil, "the late answer does not end the new one")
coroutine.resume(again, "new")
check(s.busy == 0 and stuck[1].who.computing == nil, "the new one's own does")
pcall = real

-- No flag, no name for it.
ok, got = s:Run(who, nil, function() return 5 end)
check(ok and got == 5 and next(who) == nil, "without a flag")

print(("%d checks, %d failed"):format(count, failed))
os.exit(failed == 0 and 0 or 1)
