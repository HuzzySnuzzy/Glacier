-- tools/test_names.lua: what cvars are called (GlacierModules/Config). Everything to do with
-- a body people see is avi_; one that has been renamed is found by its old name too, and
-- that name is used nowhere else.
-- Usage: lua5.1 tools/test_names.lua [repo root]

local root = arg and arg[1] or "."
local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then failed = failed + 1 print("not ok: " .. what) end
end

local function read(path)
	local f = assert(io.open(path, "rb"))
	local s = f:read("*a")
	f:close()
	return s
end

local CONFIG = root .. "/src/ReplicatedStorage/GlacierModules/Config.luau"
local config = read(CONFIG)

local defined, twice = {}, {}
for name in string.gmatch("\n" .. config, "\nDefine%(\"([%w_]+)\"") do
	if defined[name] then twice[name] = true end
	defined[name] = true
end
check(next(twice) == nil, "defined twice: " .. tostring(next(twice)))

local at, stop = string.find(config, "local RENAMED = {.-\n}\n")
check(at ~= nil, "the renamed ones are listed")
local renamed, count = {}, 0
for old, now in string.gmatch(string.sub(config, at or 1, stop or 1), "\n%s*([%w_]+) = \"([%w_]+)\"") do
	renamed[old] = now
	count = count + 1
end
check(count > 0, "...and some are there")
local taken = {}
for old, now in pairs(renamed) do
	check(defined[now], old .. " is called " .. now .. " now, which there is none of")
	check(not defined[old], old .. " is still defined, beside " .. now)
	check(not renamed[now], now .. " has been renamed again: point " .. old .. " at the last of them")
	check(not taken[now], now .. " is the new name of two: " .. old .. " and " .. tostring(taken[now]))
	taken[now] = old
end

-- A body people see: avi_.
for name in pairs(defined) do
	local l = string.lower(name)
	for _, word in ipairs({ "puppet", "avatar", "r15", "ragdoll", "holster", "jiggle", "handheld", "tail_", "ear_move", "gear_" }) do
		check(not string.find(l, word, 1, true) or string.sub(name, 1, 4) == "avi_", name .. " is to do with the body: avi_")
	end
end

-- The old names are only in that list, and in the doc that tells of them.
local list = io.popen("cd '" .. root .. "' && find src plugin docs README.md -name '*.luau' -o -name '*.md' -o -name '*.lua'")
for file in list:lines() do
	local s = read(root .. "/" .. file)
	if file == "src/ReplicatedStorage/GlacierModules/Config.luau" and at then s = string.sub(s, 1, at - 1) .. string.sub(s, stop + 1) end
	if file == "docs/AVATAR.md" then
		for old, now in pairs(renamed) do check(string.find(s, "| `" .. old .. "` | `" .. now .. "` |", 1, true) ~= nil, file .. " does not tell of " .. old) end
		for name in pairs(defined) do check(string.sub(name, 1, 4) ~= "avi_" or string.find(s, "\n| `" .. name .. "` | ", 1, true) ~= nil, file .. " does not have " .. name) end
		s = ""
	end
	for word in string.gmatch(s, "[%a_][%w_]*") do
		if renamed[word] then check(false, file .. " says " .. word .. ": it is " .. renamed[word]) end
	end
end
list:close()

if failed > 0 then print(("%d of %d checks failed"):format(failed, checks)) os.exit(1) end
print(("names: %d ok"):format(checks))
