-- tools/test_touchhud.lua [repo]: the plan of a phone's screen (GlacierModules/TouchHud):
-- on every size it knows, nothing lies on anything else, nothing is off the screen, and
-- what is a finger's is big enough; and what turns touch off. (Plain Lua 5.1.)
local root = (arg and arg[1] or ".") .. "/"
local T = assert(loadfile(root .. "src/ReplicatedStorage/GlacierModules/TouchHud.luau"))()
local n, bad = 0, 0
local function ok(c, what) n = n + 1 if not c then bad = bad + 1 print("BAD  " .. what) end end

-- What is clear of the notch, how far down Roblox's bar comes, where its buttons end.
local SCREENS = {
	{ "iPhone 17 Pro Max", 832, 440, 58, 120 }, { "iPhone 16 Pro", 750, 402, 58, 120 }, { "iPhone 14", 750, 390, 58, 120 },
	{ "iPhone 13 mini", 712, 375, 58, 120 }, { "iPhone SE", 667, 375, 58, 130 }, { "an Android phone", 800, 360, 58, 130 },
	{ "a long one", 915, 412, 58, 130 }, { "its chat button there too", 750, 390, 58, 180 }, { "Roblox's old bar", 812, 375, 36, 110 },
	{ "iPad", 1080, 810, 58, 130 }, { "iPad Pro 13", 1366, 1024, 58, 130 }, { "an Android tablet", 1280, 800, 58, 130 },
}

local function apart(a, b) return a.x + a.w <= b.x + 0.5 or b.x + b.w <= a.x + 0.5 or a.y + a.h <= b.y + 0.5 or b.y + b.h <= a.y + 0.5 end
-- A round button and a box.
local function clear(c, b)
	local x = math.max(b.x, math.min(c.x, b.x + b.w)) - c.x
	local y = math.max(b.y, math.min(c.y, b.y + b.h)) - c.y
	return x * x + y * y >= (c.r - 1) ^ 2
end
-- What is there at the same time. (The banner says what there is no news of; the feed is
-- where Zombies has its perks.)
local MIDDLE = { "prompt", "note", "low", "timers", "hint", "say", "guns", "chat" }
local MP = { "map", "zone", "health", "own", "feed", "device", "gun", "banner" }
local ZM = { "map", "zone", "health", "own", "second", "third", "stand", "body", "deepgun", "points", "beside", "news", "parts" }
for _, name in ipairs(MIDDLE) do table.insert(MP, name) table.insert(ZM, name) end

for _, s in ipairs(SCREENS) do
	for _, map in ipairs({ true, false }) do
		for _, count in ipairs({ 5, 6, 9 }) do
			local v = { w = s[2], h = s[3], top = s[4], bar = s[5], map = map }
			local p = T.Plan(v)
			local buttons = T.Buttons(v, p.S)
			-- (Zombies' dial: what stands on it, at the right; and the box and the ring.)
			local d = p.deep
			p.stand = { x = d.right - 205 * d.scale, y = d.y, w = 205 * d.scale, h = 90 * d.scale }
			p.body = { x = d.x, y = d.y + 95 * d.scale, w = d.w, h = d.h - 95 * d.scale }
			local on = s[1] .. (map and "" or ", no map")
			for _, list in ipairs({ MP, ZM }) do
				for i, a in ipairs(list) do
					if map or (a ~= "map" and a ~= "zone") then
						local A = p[a]
						ok(A.x >= -0.5 and A.y >= -0.5 and A.x + A.w <= v.w + 0.5 and A.y + A.h <= v.h + 0.5, on .. ": " .. a .. " is off the screen")
						ok(A.y >= v.top - 0.5, on .. ": " .. a .. " is under Roblox's bar")
						ok(A.w > 0 and A.h > 0, on .. ": there is room for " .. a)
						for j = i + 1, #list do
							if map or (list[j] ~= "map" and list[j] ~= "zone") then ok(apart(A, p[list[j]]), on .. ": " .. a .. " lies on " .. list[j]) end
						end
						for id, b in pairs(buttons) do ok(clear(b, A), on .. ": " .. a .. " lies under " .. id) end
					end
				end
			end
			-- The buttons among themselves, on screen, and no smaller than a thumb can find.
			for id, b in pairs(buttons) do
				ok(b.x - b.r >= 0 and b.x + b.r <= v.w and b.y + b.r <= v.h, on .. ": " .. id .. " is off the screen")
				ok(b.r >= 16, on .. ": " .. id .. " is small " .. b.r)
				for id2, c in pairs(buttons) do
					if id < id2 and not (T.DRIVING[id] or T.DRIVING[id2]) then
						ok((b.x - c.x) ^ 2 + (b.y - c.y) ^ 2 >= (b.r + c.r) ^ 2, on .. ": " .. id .. " on " .. id2)
					end
				end
			end
			ok(p.guns.w >= 4 * 44, on .. ": room for four guns " .. p.guns.w)
			ok(p.guns.h >= 26, on .. ": to be tapped " .. p.guns.h)
			ok(p.prompt.w >= 230 * p.prompt.scale, on .. ": the prompt has room " .. p.prompt.w)
			local row, r = T.Row(v, count)
			ok(#row == count and r >= 14, on .. ": the top row is small " .. r)
			for i, at in ipairs(row) do
				ok(at[1] - r >= v.bar and at[1] + r <= v.w, on .. ": the top row is on Roblox's buttons")
				ok(at[2] - r >= 0 and at[2] + r <= v.top + 1, on .. ": and in its bar")
				ok(i == 1 or at[1] - row[i - 1][1] >= 2 * r, on .. ": it is on itself")
			end
			-- The crosshair is clear of all but the banner, and that only comes near it.
			for _, name in ipairs(ZM) do ok(clear({ x = v.w / 2, y = v.h / 2, r = 14 }, p[name]), on .. ": " .. name .. " is on the crosshair") end
			ok(p.banner.y + p.banner.h <= v.h / 2 - 8, on .. ": the banner is on the crosshair")
		end
	end
end

-- Bigger buttons and a bigger dial, as a player may have them: still on the screen.
for _, size in ipairs({ 0.6, 1.2, 1.5 }) do
	local v = { w = 750, h = 390, top = 58, bar = 120, map = true, size = size }
	local p = T.Plan(v)
	for id, b in pairs(T.Buttons(v, p.S)) do ok(b.x - b.r >= 0 and b.y - b.r >= 0 and b.x + b.r <= v.w, "at " .. size .. " " .. id .. " is on it") end
	ok(p.chat.w > 60 and p.guns.w > 100, "at " .. size .. " there is room for chat " .. p.chat.w .. " and guns " .. p.guns.w)
end
-- A notch on one side only: the middle is the screen's, not the clear part's.
do
	local v = { w = 780, h = 360, top = 58, bar = 130, map = true, cx = 370, cy = 180 }
	local p = T.Plan(v)
	ok(p.prompt.middle == 370 and p.guns.middle == 370 and p.prompt.y > 190, "under the crosshair")
	for id, b in pairs(T.Buttons(v, p.S)) do ok(clear(b, p.guns) and clear(b, p.prompt), "and clear of " .. id) end
end
-- Left handed: the same, the other way round.
do
	local v = { w = 750, h = 390, top = 58, bar = 120, map = true }
	local a, b = T.Buttons(v, 300), T.Buttons(v, 300, true)
	ok(math.abs(a.fire.x + b.fire.x - 750) < 1e-6 and a.fire.y == b.fire.y and b.fire2.x > 400, "mirrored")
end
-- With no bar of Roblox's at all, the row is still on the screen.
do
	local row, r = T.Row({ w = 700, h = 380, top = 0, bar = 0 }, 5)
	ok(row[1][2] - r >= 0 and row[5][1] + r <= 700, "no bar")
end

-- THE DIAL: its four keys, not its middle, nor beside it.
ok(T.KeyOf(0, -30, 40) == "up" and T.KeyOf(30, 5, 40) == "right" and T.KeyOf(-4, 28, 40) == "down" and T.KeyOf(-30, 0, 40) == "left", "a key each")
ok(T.KeyOf(2, 2, 40) == nil and T.KeyOf(60, 0, 40) == nil and T.KeyOf(46, 0, 40) == "right", "the middle, beside it, and just off it")
do
	local up = true
	T.Dial("a", function() return up and { AbsolutePosition = { X = 100, Y = 50 }, AbsoluteSize = { X = 80, Y = 80 } } or nil end)
	ok(T.DialAt(140, 60) == "up" and T.DialAt(110, 90) == "left" and T.DialAt(300, 90) == nil, "where it is")
	ok(T.HasDial(), "there is one")
	T.Dial("b", function() return { AbsolutePosition = { X = 500, Y = 100 }, AbsoluteSize = { X = 80, Y = 80 } }, { AbsolutePosition = { X = 520, Y = 20 }, AbsoluteSize = { X = 40, Y = 60 } } end)
	ok(T.DialAt(530, 30) == "up" and T.DialAt(570, 140) == "right", "the card standing in it is its up")
	T.Dial("b", nil)
	up = false
	ok(T.DialAt(140, 60) == nil and not T.HasDial(), "not up: no keys")
	T.Dial("a", nil)
end

-- BY TOUCH, OR NOT. A phone: whatever Roblox says of a mouse came from the finger.
ok(T.After(false, "Mouse", 99, false) == true, "a phone has no mouse")
ok(T.After(true, "Mouse", 0, false) == true and T.After(true, "Gamepad", 99, false) == true, "nor a controller")
ok(T.After(false, "Touch", 0, true) == true, "a finger, whatever else is there")
-- With a mouse there too (a laptop with a touch screen; a tablet with a keyboard).
ok(T.After(true, "Mouse", 0.05, true) == true, "the mouse event that comes with a finger")
ok(T.After(false, "Mouse", 0.05, true) == false, "(and it turns nothing on)")
ok(T.After(true, "Mouse", 5, true) == false and T.After(true, "Keyboard", 5, true) == false and T.After(true, "Gamepad", 5, true) == false, "really used: the buttons go")
-- A whole game of it, on a phone: never off again.
do
	local by, off = true, 0
	for i = 1, 400 do
		by = T.After(by, i % 2 == 0 and "Touch" or "Mouse", 0, false)
		if not by then off = off + 1 end
	end
	ok(off == 0, "it never flips")
end

print(("touchhud: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
