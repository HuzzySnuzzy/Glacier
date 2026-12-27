-- Which body is yours (GlacierModules/BodyWatch): words and bodies in any order.
--   lua5.1 tools/test_bodywatch.lua .
local root = arg and arg[1] or "."
local W = dofile(root .. "/src/ReplicatedStorage/GlacierModules/BodyWatch.luau")
local n, bad = 0, 0
local function ok(v, what) n = n + 1 if not v then bad = bad + 1 print("FAIL: " .. what) end end

local world = { list = {} }
function world:GetChildren() return self.list end
local function thing(attrs)
	local t = { attrs = attrs or {} }
	function t:GetAttribute(k) return self.attrs[k] end
	return t
end
local function body(life, opts)
	opts = opts or {}
	local b = thing({ Life = life })
	b.Name = opts.name or "7RawBody"
	b.puppet = thing({ Dead = opts.dead })
	b.puppet.PrimaryPart = not opts.bare and {} or nil
	function b:FindFirstChild(k) return k == "Puppet" and not opts.none and self.puppet or nil end
	b.Parent = world
	table.insert(world.list, b)
	return b
end
local function gone(b)
	b.Parent = nil
	for i, x in ipairs(world.list) do if x == b then table.remove(world.list, i) break end end
end
local function there() for _, b in ipairs(world.list) do if b.Name == "7RawBody" then return b end end end

-- FIT
local corpse = body(1, { dead = true })
ok(not W.Fit(nil), "nothing")
ok(not W.Fit(corpse), "a dead one")
ok(not W.Fit(body(9, { name = "x", none = true })), "no puppet yet")
ok(not W.Fit(body(9, { name = "x", bare = true })), "a puppet still arriving")
ok(W.Fit(body(9, { name = "x" }), 9) and not W.Fit(world.list[#world.list], 8), "by its number")

-- WAITED FOR: the corpse is still there under the same name as the word comes.
local t = 0
local later = {}
local function wait()
	t = t + 0.1
	for i = #later, 1, -1 do if t >= later[i][1] - 1e-9 then table.remove(later, i)[2]() end end
end
local function now() return t end
later[1] = { 0.5, function() body(2) end }
local got = W.Await(world, "7RawBody", 2, wait, now, 5)
ok(got and got.attrs.Life == 2 and t < 0.7, "the new one, not the corpse")
gone(got)
ok(W.Await(world, "7RawBody", 3, wait, now, 1) == nil, "never came")
local stopAt = t + 0.3
local t0 = t
ok(W.Await(world, "7RawBody", 3, wait, now, 5, function() return t >= stopAt end) == nil and t - t0 < 0.6, "told not to bother: a newer word")

-- LOOKED AT, four times a second.
local function look(w, have, seconds)
	local said = {}
	for _ = 1, seconds * 4 do
		t = t + 0.25
		local what = W.Look(w, t, have, there())
		if what then said[#said + 1] = { what, t } if what == "leave" then have = nil elseif what == "enter" then have = there() end end
	end
	return said, have
end
gone(corpse)
local w = W.New()
local mine = body(4)
local said, have = look(w, mine, 10)
ok(#said == 0, "all is well: nothing")
gone(mine)
said, have = look(w, have, 3)
ok(#said == 1 and said[1][1] == "leave" and have == nil, "gone and nothing new: let go, once")
said, have = look(w, have, 5)
ok(#said == 0, "waiting to come back: nothing")
local new = body(5)
t0 = t
said, have = look(w, have, 5)
ok(#said == 1 and said[1][1] == "enter" and have == new and said[1][2] - t0 >= W.MISSED, "the word never came: in by itself")
-- Respawned while alive: the old one out, the new one in, the word on its way.
gone(new)
local third = body(6)
t0 = t
said, have = look(w, have, 5)
ok(#said == 1 and said[1][1] == "enter" and have == third and said[1][2] - t0 <= 0.75, "a new one there as yours goes: straight into it")
-- Dead: the corpse stays, and is not got into.
third.puppet.attrs.Dead = true
said, have = look(w, nil, 10)
ok(#said == 0, "nobody gets into their own corpse")
-- One that is still arriving is not got into until it is all there.
gone(third)
local slow = body(7, { bare = true })
said, have = look(w, nil, 4)
ok(#said == 0, "still arriving")
slow.puppet.PrimaryPart = {}
said, have = look(w, nil, 4)
ok(#said == 1 and have == slow, "and there")

if bad == 0 then print("test_bodywatch: " .. n .. " ok") else print(bad .. " NOT OK") os.exit(1) end
