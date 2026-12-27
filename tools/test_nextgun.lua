-- tools/test_nextgun.lua: Q and Triangle go round the guns you carry, every
-- time -- the order (Inventory.NextGun), the key (Player/Input), and the slot
-- in hand kept by both sides while they hear of each other late
-- (Player/Weapons.ServerSlot, PlayerLifecycleServer): the real code, outside
-- Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_nextgun.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/src/" .. p)) local s = f:read("*a") f:close() return s end
local function cut(s, from, to, keep)
	local a, a2 = s:find(from, 1, true) assert(a, from)
	local b, b2 = s:find(to, a2, true) assert(b, to)
	return s:sub(keep and a or a2 + 1, keep and b2 or b - 1)
end
local function lua51(s)
	s = s:gsub("([%w_%.]+) %+= ([^\n]+)", "%1 = %1 + (%2)")
	return s
end
local function run(code, env) return setfenv(assert(loadstring(lua51(code), "=test")), setmetatable(env, { __index = _G }))() end
math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end

local STATS = {
	M1911 = { fireRate = 300, magSize = 8 }, ak47 = { fireRate = 600, magSize = 30, slot = "primary" },
	MP40 = { fireRate = 500, magSize = 32, slot = "primary" }, Knife = { fireRate = 120, slot = "melee" },
	Shield = { fireRate = 60, slot = "any", shield = {} }, dev_nade = { slot = "utility", throwable = {} },
	Bandage = { slot = "utility", useTime = 1 },
}
local Config = { sv_select_empty = false, Values = { mp_slots = 5, mp_slots_shown = 4, mp_slotrules = "free" } }

local inv = read("ReplicatedStorage/GlacierModules/Inventory.luau")
local parts = { "local Inventory = { SLOT_COUNT = 10, SLOT_PRIMARY = 1 }\nfunction Inventory.Get(state, i) return state.slots[i] end\n"
	.. "function Inventory.SlotIndex(i) i = tonumber(i) return i and i >= 1 and i <= 10 and i or nil end\n"
	.. "function Inventory.SerializeAll(s) local out = {} for i = 1, 10 do out[i] = s.slots[i] end return out end\nfunction Inventory.SerializePool() end\n" }
for _, name in ipairs({ "ActiveCount", "ShownCount", "Stats", "IsGun", "NextGun" }) do
	table.insert(parts, cut(inv, "function Inventory." .. name .. "(", "\nend\n", true))
end
local Inventory = run(table.concat(parts, "\n") .. "\nreturn Inventory", { Config = Config, WeaponRegistry = { Stats = function(c) return STATS[c] end } })
local function slots(list) local out = {} for i, c in pairs(list) do out[i] = { class = c } end return out end

--=====================================================================
-- THE ORDER
--=====================================================================
local function round(list, at, last, presses)
	local s = { slots = slots(list), activeSlot = at }
	local out = {}
	for _ = 1, presses do
		local to = Inventory.NextGun(s, last)
		out[#out + 1] = tostring(to)
		if to then if Inventory.IsGun(s.slots[s.activeSlot]) then last = s.activeSlot end s.activeSlot = to end
	end
	return table.concat(out, " ")
end
check(round({ "M1911", "ak47" }, 1, nil, 4) == "2 1 2 1", "two guns: first, second, first")
check(round({ "M1911", "ak47", "MP40" }, 1, nil, 7) == "2 3 1 2 3 1 2", "three: first, second, third, first")
check(round({ "M1911", "ak47", "MP40", "Shield", "dev_nade" }, 2, 1, 4) == "3 1 2 3", "a shield and grenades are passed over")
check(round({ [1] = "M1911", [3] = "MP40" }, 1, nil, 3) == "3 1 3", "an empty slot too")
check(round({ "M1911", "ak47", "MP40", "Shield" }, 4, 2, 3) == "2 3 1", "off the shield: the gun you had, and on from there")
check(round({ "M1911", "ak47" }, 4, 3, 2) == "1 2", "off an empty slot, the gun before it gone: the first one")
check(round({ "M1911" }, 1, nil, 1) == "nil" and round({}, 1, nil, 1) == "nil", "one gun, or none: nowhere to go")
check(round({ "ak47", "M1911", "Knife", "dev_nade" }, 1, nil, 3) == "2 1 2", "the knife is not a gun")
check(round({ "ak47", "M1911", "Knife" }, 3, 2, 2) == "2 1", "off the knife: the gun you had")
check(not Inventory.IsGun({ class = "Bandage" }) and not Inventory.IsGun(nil) and not Inventory.IsGun({ class = "gone" }), "nor is a bandage")
local throwing = { slots = slots({ "M1911", "ak47", "MP40", [5] = "dev_nade" }), activeSlot = 5 }
check(Inventory.NextGun(throwing, 2) == 2 and Inventory.NextGun(throwing, 2, true) == 3, "in the middle of a throw: on to the next, not back to the same")
throwing.slots[1], throwing.slots[3] = nil, nil
check(Inventory.NextGun(throwing, 2, true) == 2, "with no other, back to it")

--=====================================================================
-- THE KEY, AND THE TWO SIDES HEARING OF EACH OTHER LATE
--=====================================================================
local input = read("ServerScriptService/Glacier1/Player/Input.luau")
local weapons = read("ServerScriptService/Glacier1/Player/Weapons.luau")
local life = read("ServerScriptService/Glacier1/PlayerLifecycleServer.server.luau")
local now, wire = 0, {}
local function post(late, f) wire[#wire + 1] = { at = now + late, f = f } end
local function deliver()
	-- (In order each way, as a remote's are.)
	local due = wire wire = {}
	for _, w in ipairs(due) do if w.at <= now then w.f() else wire[#wire + 1] = w end end
end

local function game(late)
	local State = { slots = {}, activeSlot = 1 }
	local handler
	local client, Lifecycle_API
	local Sync = {
		FireClient = function(_, _, packet) post(late, function() client.take(packet) end) end,
		OnServerEvent = { Connect = function(_, f) handler = f end },
		FireServer = function(_, packet) post(late, function() handler("me", packet) end) end,
	}
	local server = run([[
		local Lifecycle_API, inventories = {}, {}
	]] .. cut(life, "local function pushInventory(plr)", "\nend\n", true) .. "\n"
		.. cut(life, "function Lifecycle_API.SetActiveSlot(plr, slot, theirs)", "\nend\n", true) .. "\n"
		.. cut(life, "InventorySync.OnServerEvent:Connect(function(plr, packet)", "\nend)\n", true) .. [[
		return { API = Lifecycle_API, inventories = inventories, push = pushInventory }
	]], { Inventory = Inventory, InventorySync = Sync })
	local Input = run("local Input = {}\n" .. cut(input, "local function holdable(index)", "\nend\n", true) .. "\n"
		.. cut(input, "function Input.HoldSlot(index)", "\nend\n", true) .. "\n"
		.. cut(input, "local function selectSlot(index, force)", "\nend\n", true) .. [[

		Input.SelectSlot = selectSlot
		local function applyPressInner(name)
			if name == "nextgun" then]] .. cut(input, 'elseif name == "nextgun" then', 'elseif name == "+use"') .. [[
			end
		end
		Input.Press = applyPressInner
		return Input]], { Inventory = Inventory, State = State, Config = Config })
	local Weapons = run("local Weapons = {}\nlocal lastReportedSlot\n" .. cut(weapons, "local reports = 0", "\nlocal function serviceInventoryRequests()"):gsub("^", "local reports = 0") .. [[

		Weapons.Report = reportActiveSlot
		return Weapons]], { Inventory = Inventory, State = State, Input = Input, remote = function() return Sync end })
	client = {
		State = State, press = function(name) Input.Press(name or "nextgun") end, frame = function() Weapons.Report() end, select = Input.SelectSlot,
		take = function(packet)
			State.slots = packet.slots
			Weapons.ServerSlot(packet.activeSlot, tonumber(packet.heard), packet.moved ~= false)
		end,
	}
	server.inventories.me = { slots = {}, activeSlot = 1 }
	return client, server
end
local function frames(client, k)
	for _ = 1, k do now = now + 1 / 60 deliver() client.frame() end
end
-- What the mode does: a gun into a slot and straight into their hands.
local function give(server, slot, class)
	server.inventories.me.slots[slot] = { class = class }
	server.API.SetActiveSlot("me", slot)
	server.push("me")
end

for _, late in ipairs({ 0, 0.04, 0.15 }) do
	local tag = (" (%d ms)"):format(late * 1000)
	local c, s = game(late)
	give(s, 1, "M1911") frames(c, 40)
	check(c.State.activeSlot == 1, "a life starts with the pistol" .. tag)
	c.press() check(c.State.activeSlot == 1, "nothing else to switch to")
	give(s, 2, "ak47") frames(c, 40)
	check(c.State.activeSlot == 2, "a gun bought is in your hands" .. tag)
	-- Off the wall, and the very first press: this is what did nothing.
	c.press() check(c.State.activeSlot == 1, "the first switch after buying it" .. tag)
	-- Ammo picked up in the same moment: the server still has them on the other.
	s.push("me") frames(c, 40)
	check(c.State.activeSlot == 1 and s.inventories.me.activeSlot == 1, "a push already on its way does not undo it" .. tag)
	c.press() frames(c, 1) s.push("me") frames(c, 40)
	check(c.State.activeSlot == 2 and s.inventories.me.activeSlot == 2, "nor one sent before it was heard of" .. tag)
	give(s, 3, "MP40") frames(c, 40)
	local seen = {}
	for _ = 1, 6 do c.press() seen[#seen + 1] = c.State.activeSlot frames(c, 2) s.push("me") end
	frames(c, 60)
	check(table.concat(seen, " ") == "1 2 3 1 2 3" and c.State.activeSlot == 3 and s.inventories.me.activeSlot == 3, "three guns, pressed fast, with pushes all the while" .. tag .. ": " .. table.concat(seen, " "))
	-- Something else in hand, and back.
	s.inventories.me.slots[4] = { class = "Shield" } s.push("me") frames(c, 40)
	c.select(4) frames(c, 40) c.press()
	check(c.State.activeSlot == 3, "off the shield, the gun you had" .. tag) frames(c, 40)
	-- The server moves them: that is obeyed, whatever they pressed meanwhile.
	c.press() s.inventories.me.slots[2] = { class = "ak47" } give(s, 2, "ak47") frames(c, 60)
	check(c.State.activeSlot == 2 and s.inventories.me.activeSlot == 2, "a gun put in your hands stays there, on both sides" .. tag .. ": " .. c.State.activeSlot .. " " .. s.inventories.me.activeSlot)
	-- A shot from the slot they are on gets there before their report.
	c.press() s.API.SetActiveSlot("me", 3, true) c.press() s.push("me") frames(c, 60)
	check(c.State.activeSlot == 1 and s.inventories.me.activeSlot == 1, "a shot's own slot is not taken for a move" .. tag)
	-- The gun in hand taken away: what the server says.
	s.inventories.me.slots[1] = nil s.API.SetActiveSlot("me", 2) s.push("me") frames(c, 60)
	check(c.State.activeSlot == 2, "the one in hand gone: the server's" .. tag)
	c.press() check(c.State.activeSlot == 3, "and round again past the gap" .. tag) frames(c, 40)
	c.press() check(c.State.activeSlot == 2, "") frames(c, 40)
	-- Hands put away on purpose (slot 0): nothing the server says of ammo or stacks puts a gun
	-- back in them, but being given one does.
	c.select(0, true) s.push("me") frames(c, 40) s.push("me") frames(c, 40)
	check(c.State.activeSlot == 0, "put away, and it stays away" .. tag .. ": " .. c.State.activeSlot)
	give(s, 3, "MP40") frames(c, 40)
	check(c.State.activeSlot == 3, "until a gun is put in them" .. tag) frames(c, 40) c.select(2) frames(c, 40)
	-- Last slot is still a command of its own.
	c.press("lastinv") check(c.State.activeSlot == 3, "lastinv: the slot before" .. tag)
end

-- Anything at all, at any moment: a press is never undone, and both agree in the end.
math.randomseed(7)
for try = 1, 300 do
	local c, s = game(math.random() * 0.2)
	give(s, 1, "M1911") give(s, 2, "ak47") if try % 2 == 0 then give(s, 3, "MP40") end
	frames(c, 60)
	local ok = true
	for _ = 1, 60 do
		local r = math.random(12)
		local was = c.State.activeSlot
		if r <= 3 then c.press() ok = ok and c.State.activeSlot ~= was
		elseif r <= 6 then s.push("me")
		elseif r == 7 then give(s, math.random(2), "ak47") frames(c, 30) end
		was = c.State.activeSlot
		if r <= 6 then frames(c, math.random(1, 8)) ok = ok and c.State.activeSlot == was end
	end
	frames(c, 60)
	check(ok, "a switch was undone, or did nothing (try " .. try .. ")")
	check(c.State.activeSlot == s.inventories.me.activeSlot, "the two sides disagree in the end (try " .. try .. ")")
	if bad > 5 then break end
end

--=====================================================================
-- THE KEYS THEMSELVES
--=====================================================================
check(input:find('{ "q", "nextgun" }', 1, true) and input:find('{ "buttony", "nextgun" }', 1, true), "Q and Triangle are it")
local binds = {}
local function load_(v, q, y)
	binds = { q = q, buttony = y }
	run(cut(input, "	-- Q AND TRIANGLE went back", "	-- MELEE is V and R3 now."):gsub("^[^\n]*\n", ""),
		{ data = { v = v }, binds = binds, Input = { Bind = function(k, c) binds[k] = c end } })
	return binds.q .. " " .. binds.buttony
end
check(load_(nil, "lastinv", "lastinv") == "nextgun nextgun", "a profile from before is moved over")
check(load_(nil, "drop", "+use") == "drop +use", "not keys that were given something else")
check(load_(2, "lastinv", "nextgun") == "lastinv nextgun", "nor what is chosen since")

if bad == 0 then print(("test_nextgun: ok (%d checks)"):format(n)) end
